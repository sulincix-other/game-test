class_name BuildingEntity
extends Node3D
## Runtime skirmish building. Holds health, construction progress and visuals.
##
## Gameplay authority lives in SkirmishWorld; this entity only exposes state and
## small mutation helpers ([method advance_construction], its [UnitState]).
## Extends Node3D (not StaticBody3D) and adds no physics collider so ground
## picking raycasts are not intercepted by building volumes and no unused
## PhysicsServer body is created per building.

signal construction_completed()

## Kept at 1.0 for API compatibility: construction no longer scales VisualRoot
## (progress is shown only by the staged BuildingConstructionVisual).
const CONSTRUCTION_MIN_SCALE: float = 1.0
## Team banner pole height for tier 1; each upgrade tier adds a step so tiered
## buildings read at a glance without changing footprint or collision.
const TIER_BANNER_BASE_HEIGHT: float = 2.8
const TIER_BANNER_HEIGHT_STEP: float = 0.45
const TEAM_FALLBACK_COLORS: Dictionary = {
	1: Color("#3f7fbf"),
	2: Color("#bf4a3f"),
}

var entity_id: int = 0
var definition: BuildingDefinition = null
var owner_player_id: int = 0

var _state: UnitState = null
var _constructed: bool = false
var _canceled: bool = false
var _natural_feature: bool = false
## Completed ditch water-fill state (true when connected to navigable water).
var _ditch_water_filled: bool = false
var _construction_progress: float = 0.0
var _upgrading: bool = false
var _upgrade_progress: float = 0.0
var _upgrade_target: BuildingDefinition = null
var _selected: bool = false
var _visual_root: Node3D = null
var _primary_model: Node3D = null
## Unfinished construction sites defer the (hidden) finished model build until
## the partial-shell stage or completion, keeping request_build off the frame
## spike path.
var _site_model_pending: bool = false
var _foundation: Node3D = null
var _construction_visual: BuildingConstructionVisual = null
var _aura_visual: BuildingAuraVisual = null
var _selection_indicator: MeshInstance3D = null
var _last_cue_mode: int = -1
var _damage_visual: BuildingDamageVisual = null
## Resolved stat overrides from technology/age effects (empty = definition stats).
var _resolved_stats: Dictionary = {}
## Pure runtime state for worker-tended Fields (null for every other building).
var _field_state: FieldState = null
## Foundation skirt depth relative to the building anchor (deeper for wall/gate
## segments on steep mountain slopes; standard depth elsewhere).
var foundation_skirt_depth: float = BuildingGrounding.SKIRT_DEPTH
const BuildingVisualHydration = preload("res://scripts/presentation/buildings/building_visual_hydration.gd")
## Presentation hydration deferral flags (drained by [BuildingVisualHydration]).
var _visual_hydration_queued: bool = false
var _pending_upgrade_rebuild: bool = false


## Configures the building before it enters the tree. Call once per instance.
## [param p_stats] optionally carries resolved stats from
## [method SkirmishTechBonuses.resolve_building_stats]; empty keeps base stats.
func setup(
	p_entity_id: int,
	p_definition: BuildingDefinition,
	p_owner_player_id: int,
	p_constructed: bool = false,
	p_stats: Dictionary = {}
) -> void:
	entity_id = p_entity_id
	definition = p_definition
	owner_player_id = p_owner_player_id
	_resolved_stats = _sanitize_resolved_stats(p_stats)
	_state = UnitState.new(owner_player_id, _base_max_health())
	_constructed = p_constructed
	_construction_progress = 1.0 if p_constructed else 0.0
	name = "Building_%d" % entity_id
	_ensure_visuals()
	_update_construction_visual()


func _ready() -> void:
	_ensure_visuals()
	_update_construction_visual()


## Watches the colorblind palette setting so team tints, banner emblems and
## selection ring patterns refresh live without restarting the match.
func _process(_delta: float) -> void:
	var mode: int = AccessibilityPalette.get_active_mode()
	if mode != _last_cue_mode:
		_apply_team_visuals()


func _is_friendly_owner() -> bool:
	return owner_player_id == TeamColors.PLAYER_ID


func get_state() -> UnitState:
	return _state


func get_definition() -> BuildingDefinition:
	return definition


func get_health() -> float:
	return _state.get_current_health() if _state != null else 0.0


func get_max_health() -> float:
	return _state.get_max_health() if _state != null else 0.0


## Effective attack damage for towers used by the world tower tick.
func get_attack_damage() -> float:
	if _resolved_stats.has("attack_damage"):
		return float(_resolved_stats["attack_damage"])
	return definition.attack_damage if definition != null else 0.0


## Vision radius in metres (definition value; fallback 10.0 when unavailable
## or invalid). Only alive, constructed buildings provide fog vision.
func get_vision_range() -> float:
	if definition == null:
		return 10.0
	var value: float = definition.vision_range
	if not is_finite(value) or value < 0.0:
		return 10.0
	return value


## Installs resolved stat overrides and rescales live health preserving the
## current health ratio. Existing buildings are never killed or revived.
func apply_resolved_stats(stats: Dictionary) -> void:
	_resolved_stats = _sanitize_resolved_stats(stats)
	if _state == null or not is_alive():
		return
	_state.rescale_max_health(_base_max_health(), true)


func _base_max_health() -> float:
	if _resolved_stats.has("max_health"):
		return float(_resolved_stats["max_health"])
	return definition.max_health if definition != null else 1.0


func _sanitize_resolved_stats(stats: Dictionary) -> Dictionary:
	var sanitized: Dictionary = {}
	if stats.is_empty():
		return sanitized
	var health: Variant = stats.get("max_health")
	if _is_valid_stat_number(health, 0.0, false):
		sanitized["max_health"] = float(health)
	var damage: Variant = stats.get("attack_damage")
	if _is_valid_stat_number(damage, 0.0, true):
		sanitized["attack_damage"] = float(damage)
	return sanitized


func _is_valid_stat_number(value: Variant, minimum: float, allow_equal: bool) -> bool:
	var value_type: int = typeof(value)
	if value_type != TYPE_FLOAT and value_type != TYPE_INT:
		return false
	var number: float = float(value)
	if not is_finite(number):
		return false
	return number >= minimum if allow_equal else number > minimum


func is_alive() -> bool:
	return _state != null and _state.is_alive() and not _canceled


## True once the owning player canceled this construction site. Canceled sites
## are immediately removed from the world and report not alive so stale
## references cannot complete, upgrade or refund again.
func is_canceled() -> bool:
	return _canceled


## Marks this site canceled and clears selection/upgrade state. Called by the
## authoritative world after the single refund has been issued.
func mark_canceled() -> void:
	if _canceled:
		return
	_canceled = true
	_selected = false
	if _selection_indicator != null and is_instance_valid(_selection_indicator):
		_selection_indicator.visible = false
	cancel_upgrade()


func is_constructed() -> bool:
	return _constructed and not _canceled


func get_construction_progress() -> float:
	return _construction_progress


func get_footprint_radius() -> float:
	if definition == null:
		return 1.0
	return definition.get_footprint_radius()


## World yaw of the building footprint (walls/gates may be rotated; ordinary
## buildings always face 0).
func get_yaw() -> float:
	return rotation.y


## Axis-aligned XZ footprint half extents (no rotation applied).
func get_footprint_half_extents() -> Vector2:
	if definition == null:
		return Vector2(1.0, 1.0)
	return definition.footprint * 0.5


## Advances construction by [param amount] (0..1 units of total progress).
## Returns true when this call completed the building. Ignored once complete
## or after death; excess progress beyond 100% is clamped away.
func advance_construction(amount: float) -> bool:
	if _constructed or not is_alive() or amount <= 0.0 or not is_finite(amount):
		return false
	_construction_progress = minf(_construction_progress + amount, 1.0)
	if _construction_progress >= 1.0 - 0.00001:
		_construction_progress = 1.0
		_constructed = true
		_update_construction_visual()
		construction_completed.emit()
		return true
	_update_construction_visual()
	return false


# --- In-place upgrades ------------------------------------------------------

func is_upgrading() -> bool:
	return _upgrading


func get_upgrade_progress() -> float:
	return _upgrade_progress


func get_upgrade_target_id() -> StringName:
	return _upgrade_target.building_id if _upgrade_target != null else &""


func get_upgrade_target_definition() -> BuildingDefinition:
	return _upgrade_target


## Starts an in-place upgrade to [param target_def]. Requires a completed, alive
## building that is not already upgrading.
func begin_upgrade(target_def: BuildingDefinition) -> bool:
	if not _constructed or not is_alive() or _upgrading or target_def == null:
		return false
	_upgrade_target = target_def
	_upgrading = true
	_upgrade_progress = 0.0
	return true


## Advances upgrade progress by [param amount] (0..1 of total work). Returns
## true when progress reaches 100% (clamped); the world then calls
## [method complete_upgrade].
func advance_upgrade(amount: float) -> bool:
	if not _upgrading or not is_alive() or amount <= 0.0 or not is_finite(amount):
		return false
	_upgrade_progress = clampf(_upgrade_progress + amount, 0.0, 1.0)
	return _upgrade_progress >= 1.0 - 0.00001


## Drops an active upgrade without swapping tier or refunding cost.
func cancel_upgrade() -> void:
	_upgrading = false
	_upgrade_progress = 0.0
	_upgrade_target = null


## Swaps in the upgrade target's definition, restores health to the new maximum
## (resolved from [param p_stats] when provided, else the definition's base
## stats), clears the upgrade state and rebuilds visuals for the new tier.
func complete_upgrade(p_stats: Dictionary = {}) -> bool:
	if not _upgrading or _upgrade_target == null or not is_alive():
		return false
	var target_def: BuildingDefinition = _upgrade_target
	definition = target_def
	_resolved_stats = _sanitize_resolved_stats(p_stats)
	if _state != null:
		_state.upgrade_max_health(_base_max_health(), true)
	_upgrading = false
	_upgrade_progress = 0.0
	_upgrade_target = null
	_field_state = null
	_pending_upgrade_rebuild = true
	BuildingVisualHydration.enqueue(self)
	if definition.is_field():
		ensure_field_state(true)
	return true


func get_entity_kind() -> StringName:
	return &"building"


func get_display_name() -> String:
	return definition.display_name if definition != null else "Building"


func get_selection_radius() -> float:
	return get_footprint_radius()


func is_selectable() -> bool:
	return is_alive() and not _natural_feature


## True when this entity may be directly picked/ordered as an attack target.
## Completed natural bridges are excluded (they remain destructible only via
## non-targeted area/splash damage).
func is_attack_targetable() -> bool:
	return is_alive() and not _natural_feature


## True once a completed bridge/ditch converted into a non-selectable natural
## feature.
func is_natural_feature() -> bool:
	return _natural_feature


## True for diggable ditch definitions.
func is_ditch() -> bool:
	return definition != null and definition.is_ditch


## True when this completed ditch currently holds navigable water.
func is_ditch_water_filled() -> bool:
	return is_ditch() and _ditch_water_filled


## Updates the authoritative water-fill visual state (toggles the water mesh).
## Dry/filled is recomputed by SkirmishWorld from connected ditch components.
func set_ditch_water_filled(filled: bool) -> void:
	if not is_ditch():
		_ditch_water_filled = false
		return
	if _ditch_water_filled == filled:
		return
	_ditch_water_filled = filled
	DitchModel.apply_water_state(_primary_model, _ditch_water_filled)


## Turns a completed bridge into an ownerless natural feature: no selection,
## team markings, damage fire, construction visuals or health bar, while the
## authoritative health/damage/death pipeline remains active.
func mark_natural_feature() -> void:
	if _natural_feature:
		return
	_natural_feature = true
	_selected = false
	if _selection_indicator != null and is_instance_valid(_selection_indicator):
		_selection_indicator.visible = false
	if _damage_visual != null and is_instance_valid(_damage_visual):
		_damage_visual.queue_free()
		_damage_visual = null
	if _visual_root != null:
		_rebuild_visuals()


func set_selected(selected: bool) -> void:
	_selected = selected and is_selectable()
	if _selection_indicator != null:
		_selection_indicator.visible = _selected


func is_selected() -> bool:
	return _selected


func get_visual_root() -> Node3D:
	return _visual_root


## Finished building model node under VisualRoot (or fallback primitive).
func get_primary_model() -> Node3D:
	if _visual_hydration_queued or _pending_upgrade_rebuild:
		_flush_pending_visual_hydration()
	if _primary_model != null and is_instance_valid(_primary_model):
		return _primary_model
	return null


## Presentation-only staged construction visual (always a VisualRoot child).
func get_construction_visual() -> BuildingConstructionVisual:
	if _visual_hydration_queued or _pending_upgrade_rebuild:
		_flush_pending_visual_hydration()
	if _construction_visual != null and is_instance_valid(_construction_visual):
		return _construction_visual
	return null


## Presentation-only: drains this building's deferred primary-model/upgrade
## visual setup synchronously (tests, getters, or presentation callbacks).
func _flush_pending_visual_hydration() -> void:
	if _visual_hydration_queued or _pending_upgrade_rebuild:
		_hydrate_pending_visual()


func _hydrate_pending_visual() -> void:
	_visual_hydration_queued = false
	if _pending_upgrade_rebuild:
		_pending_upgrade_rebuild = false
		_rebuild_visuals()
		return
	if _site_model_pending and definition != null and _visual_root != null:
		var stage_now: int = BuildingConstructionVisual.stage_for_progress(
			_construction_progress, _constructed
		)
		if stage_now >= BuildingConstructionVisual.STAGE_SHELL_SCAFFOLD:
			_ensure_primary_model_visual()
		if _site_model_pending:
			if _construction_visual != null and is_instance_valid(_construction_visual):
				_construction_visual.update_state(minf(_construction_progress, 0.99), false)
			_refresh_aura_visual()
		else:
			_update_construction_visual()


## Presentation-only aura visual; null for buildings without an aura ability.
func get_aura_visual() -> BuildingAuraVisual:
	if _aura_visual != null and is_instance_valid(_aura_visual):
		return _aura_visual
	return null


## Base VisualRoot scale captured by [ProceduralAnimator.configure]. Always ONE:
## buildings never grow/squash while under construction. Kept for animator API.
func get_visual_base_scale() -> Vector3:
	return Vector3.ONE


## VisualRoot rest scale the entity wants right now. Always ONE at every
## construction progress: only the staged ConstructionVisual shows progress.
## Kept for binder/animator rest-scale restoration compatibility.
func get_visual_rest_scale() -> Vector3:
	return Vector3.ONE


# --- Worker-tended Field state ------------------------------------------------

func is_field() -> bool:
	return definition != null and definition.is_field()


## Creates or re-initialises the Field state from the current definition.
## [param ready] fills the field immediately (completed building); false resets
## it to the pre-construction depleted state. Clears the state for non-fields.
func ensure_field_state(ready: bool) -> void:
	if not is_field():
		_field_state = null
		return
	if _field_state == null:
		_field_state = FieldState.new()
	if not _field_state.configure(definition):
		_field_state = null
		return
	if ready:
		_field_state.fill()
	else:
		_field_state.reset_for_construction()
	_reapply_field_visual()
	_refresh_aura_visual()


## Field runtime state, or null when this building is not a Field.
func get_field_state() -> FieldState:
	return _field_state


## Toggles the `FieldCrops` (ready) and `FieldStubble` (not ready) model groups
## anywhere under the visual root. No-op when the model has no such groups.
func apply_field_visual(state: StringName) -> void:
	if _visual_root == null:
		return
	var crops_visible: bool = state == FieldState.STATE_READY
	_set_field_group_visible(_visual_root, "FieldCrops", crops_visible)
	_set_field_group_visible(_visual_root, "FieldStubble", not crops_visible)
	_refresh_aura_visual()


func _reapply_field_visual() -> void:
	if _field_state != null:
		apply_field_visual(_field_state.get_state())


func _set_field_group_visible(root: Node, group_name: String, visible_flag: bool) -> void:
	for child: Node in root.get_children():
		if child is Node3D and String(child.name) == group_name:
			(child as Node3D).visible = visible_flag
		_set_field_group_visible(child, group_name, visible_flag)


func _uses_lazy_site_model() -> bool:
	return (
		not _constructed and not _natural_feature and definition != null
		and not definition.is_ditch and not definition.is_bridge
	)


func _ensure_primary_model_visual() -> void:
	if _primary_model != null and is_instance_valid(_primary_model):
		return
	if _visual_root == null or definition == null:
		return
	_site_model_pending = false
	_primary_model = _build_primary_model()
	_visual_root.add_child(_primary_model)
	_insert_foundation(_primary_model)
	_apply_team_visuals()
	_ensure_damage_visual()
	_reapply_field_visual()
	_ensure_construction_visual()
	_ensure_aura_visual()


func _ensure_visuals() -> void:
	if _visual_root != null or definition == null:
		return
	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	add_child(_visual_root)
	_site_model_pending = _uses_lazy_site_model()
	if not _site_model_pending:
		_primary_model = _build_primary_model()
		_visual_root.add_child(_primary_model)
		_insert_foundation(_primary_model)
	_selection_indicator = SkirmishSelectionIndicator.create(
		SkirmishSelectionIndicator.building_ring_radius(get_footprint_radius()),
		0.12, _is_friendly_owner(), owner_player_id, true
	)
	add_child(_selection_indicator)
	if _selected:
		_selection_indicator.visible = true
	if _site_model_pending:
		_ensure_construction_visual()
		return
	_apply_team_visuals()
	_ensure_damage_visual()
	_reapply_field_visual()
	_ensure_construction_visual()
	_ensure_aura_visual()


## Raw building model PackedScene templates keyed by model key; completed and
## scaffolding buildings instantiate shared-resource templates instead of
## rebuilding 100+ primitive meshes inside the simulation tick.
static var _primary_model_template_cache: Dictionary = {}
static var _primary_model_bounds_cache: Dictionary = {}


## Pre-builds and caches the raw model PackedScene template for a definition
## without spawning a live building; used by match loading so first upgrades
## and completions do not pay primitive model construction on sim ticks.
static func prewarm_primary_template(def: BuildingDefinition) -> bool:
	if def == null or def.is_ditch or def.is_bridge:
		return false
	var key_text: String = String(def.model_key)
	if _primary_model_template_cache.has(key_text):
		return true
	var model: Node3D = PlaceholderModelFactory.build_model(def.model_key)
	if model == null:
		return false
	var packed := PackedScene.new()
	if _set_template_owners(model, model) and packed.pack(model) == OK:
		_primary_model_template_cache[key_text] = packed
	if not _primary_model_bounds_cache.has(key_text):
		_primary_model_bounds_cache[key_text] = BuildingGrounding.model_bounds(model)
	model.free()
	return _primary_model_template_cache.has(key_text)


## Fills [StaticModelBatcher]'s merged-mesh cache for this building type using
## the same domain key [method SkirmishAnimationController._ambient_sync_model]
## uses when a building completes, without touching live entity visuals.
static func prewarm_batched_model(def: BuildingDefinition) -> bool:
	if def == null or def.is_ditch or def.is_bridge:
		return false
	var model: Node3D = PlaceholderModelFactory.build_model(def.model_key)
	if model == null:
		return false
	var stats: Dictionary = StaticModelBatcher.merge_model(
		model, "building|%s|%s" % [String(def.building_id), String(def.model_key)]
	)
	var built: bool = int(stats.get("after", 0)) > 0
	model.free()
	return built


static func _set_template_owners(node: Node, owner: Node) -> bool:
	for child: Node in node.get_children():
		child.owner = owner
		if not _set_template_owners(child, owner):
			return false
	return true


## Builds the finished model (factory output) or the primitive fallback.
func _build_primary_model() -> Node3D:
	var model: Node3D = null
	if definition.is_ditch:
		model = DitchModel.build(_ditch_water_filled)
	elif definition.is_bridge:
		model = WoodenBridgeModel.build()
	else:
		var model_key_text: String = String(definition.model_key)
		var cached_variant: Variant = _primary_model_template_cache.get(model_key_text)
		if cached_variant is PackedScene:
			model = (cached_variant as PackedScene).instantiate() as Node3D
		else:
			model = PlaceholderModelFactory.build_model(definition.model_key)
			if model != null:
				var packed := PackedScene.new()
				if _set_template_owners(model, model) and packed.pack(model) == OK:
					_primary_model_template_cache[model_key_text] = packed
				if not _primary_model_bounds_cache.has(model_key_text):
					_primary_model_bounds_cache[model_key_text] = BuildingGrounding.model_bounds(model)
	if model != null:
		return model
	return _build_fallback_visual()


## Presentation-only: team-colored accents, footprint disc and building banner.
## Idempotent; safe to call again after a VisualRoot rebuild.
func _apply_team_visuals() -> void:
	_last_cue_mode = AccessibilityPalette.get_active_mode()
	if _natural_feature:
		if _visual_root != null:
			TeamColorApplier.remove_gate_marker(_visual_root)
		if _selection_indicator != null and is_instance_valid(_selection_indicator):
			_selection_indicator.visible = false
		return
	if _visual_root != null:
		var team_color: Color = TeamColors.get_team_color(owner_player_id)
		# Wall/gate tiles never carry the large generic team banner; gates get a
		# distinct tall twin-post arch + pennant marker instead.
		TeamColorApplier.apply_to_model(
			_visual_root,
			team_color,
			get_footprint_radius() + 0.22,
			not is_wall_building(),
			get_tier_banner_height(),
			owner_player_id,
			get_tier_level()
		)
		if is_gate_building():
			TeamColorApplier.apply_gate_marker(_visual_root, team_color, owner_player_id)
		else:
			TeamColorApplier.remove_gate_marker(_visual_root)
	if _selection_indicator != null:
		SkirmishSelectionIndicator.apply_style(
			_selection_indicator,
			SkirmishSelectionIndicator.building_ring_radius(get_footprint_radius()),
			0.12,
			_is_friendly_owner(),
			owner_player_id,
			_last_cue_mode,
			true
		)
		_selection_indicator.visible = _selected


## Presentation-only tier cue: higher tiers carry a taller team banner.
func get_tier_banner_height() -> float:
	var tier: int = get_tier_level()
	var extra_tiers: int = maxi(tier - BuildingDefinition.MIN_TIER_LEVEL, 0)
	return TIER_BANNER_BASE_HEIGHT + TIER_BANNER_HEIGHT_STEP * float(extra_tiers)


## Authored building tier level (1..3); 1 when no definition is bound.
func get_tier_level() -> int:
	if definition == null:
		return 1
	return clampi(definition.tier_level, BuildingDefinition.MIN_TIER_LEVEL, BuildingDefinition.MAX_TIER_LEVEL)


## True for wall/gate tile buildings (tagged `wall`/`gate` or authored is_gate).
func is_wall_building() -> bool:
	if definition == null:
		return false
	return definition.tags.has(&"wall") or definition.tags.has(&"gate") or definition.is_gate


## True only for gate buildings (tagged `gate` or authored is_gate).
func is_gate_building() -> bool:
	if definition == null:
		return false
	return definition.is_gate or definition.tags.has(&"gate")


func _ensure_damage_visual() -> BuildingDamageVisual:
	if _damage_visual == null or not is_instance_valid(_damage_visual):
		_damage_visual = BuildingDamageVisual.attach(self)
	return _damage_visual


## Presentation-only damage/burning/rubble controller attached to this building.
func get_damage_visual() -> BuildingDamageVisual:
	if _damage_visual != null and is_instance_valid(_damage_visual):
		return _damage_visual
	return null


func _rebuild_visuals() -> void:
	if _visual_root == null:
		_ensure_visuals()
	else:
		for child: Node in _visual_root.get_children():
			_visual_root.remove_child(child)
			child.queue_free()
		_primary_model = null
		_foundation = null
		_construction_visual = null
		_primary_model = _build_primary_model()
		_visual_root.add_child(_primary_model)
		_insert_foundation(_primary_model)
		_visual_root.scale = Vector3.ONE
	if _selection_indicator != null and is_instance_valid(_selection_indicator):
		remove_child(_selection_indicator)
		_selection_indicator.queue_free()
	_selection_indicator = SkirmishSelectionIndicator.create(
		SkirmishSelectionIndicator.building_ring_radius(get_footprint_radius()),
		0.12, _is_friendly_owner(), owner_player_id, true
	)
	add_child(_selection_indicator)
	_selection_indicator.visible = _selected and not _natural_feature
	# VisualRoot contents were replaced: re-apply team colors (disc/banner live
	# under VisualRoot) and refresh damage/fire scaling for the new definition.
	_apply_team_visuals()
	if _natural_feature:
		_construction_visual = null
		_update_construction_visual()
		return
	var damage_visual: BuildingDamageVisual = _ensure_damage_visual()
	if damage_visual != null:
		damage_visual.refresh_for_definition()
	_reapply_field_visual()
	_ensure_construction_visual()
	_ensure_aura_visual()
	_update_construction_visual()


## Presentation-only: inserts the neutral stone [code]Foundation[/code] plinth
## (slab + deep skirt) as the first child of [code]VisualRoot[/code], sized from
## the freshly built [param model] bounds and the definition footprint. Living
## under VisualRoot means building yaw applies to it, and [_apply_team_visuals]
## never recolors its neutral stone material. Skipped for unsupported
## definitions (fields, water buildings, campfires).
func _insert_foundation(model: Node3D) -> void:
	if _visual_root == null or definition == null:
		return
	if definition.is_ditch:
		# Ditches are cut into the terrain; a raised stone plinth would bury
		# or cover the trench and water surface.
		return
	if not BuildingGrounding.is_supported(definition.building_id, definition):
		return
	var bounds: AABB = AABB()
	if model != null:
		var bounds_key: String = String(definition.model_key)
		var cached_bounds: Variant = _primary_model_bounds_cache.get(bounds_key)
		if cached_bounds is AABB:
			bounds = cached_bounds as AABB
		else:
			bounds = BuildingGrounding.model_bounds(model)
			_primary_model_bounds_cache[bounds_key] = bounds
	var margin: float = BuildingGrounding.margin_for(definition)
	var foundation: Node3D = BuildingGrounding.build_foundation(
		bounds, definition.footprint, margin, foundation_skirt_depth
	)
	if foundation == null:
		return
	_visual_root.add_child(foundation)
	_visual_root.move_child(foundation, 0)
	_foundation = foundation


func _build_fallback_visual() -> MeshInstance3D:
	var box := BoxMesh.new()
	var footprint: Vector2 = definition.footprint if definition != null else Vector2(2.2, 2.2)
	box.size = Vector3(footprint.x * 0.8, 2.2, footprint.y * 0.8)
	var material := StandardMaterial3D.new()
	var fallback_color: Color = TEAM_FALLBACK_COLORS.get(owner_player_id, Color("#8a8a8a")) as Color
	material.albedo_color = fallback_color
	var instance := MeshInstance3D.new()
	instance.name = "FallbackVisual"
	instance.mesh = box
	instance.material_override = material
	instance.position = Vector3(0.0, 1.1, 0.0)
	return instance


func _update_construction_visual() -> void:
	if _visual_root == null:
		return
	# Construction progress is shown only by the staged ConstructionVisual:
	# the root never grows/squashes, so unfinished sites render full-size.
	_visual_root.scale = Vector3.ONE
	var stage_now: int = BuildingConstructionVisual.stage_for_progress(
		_construction_progress, _constructed
	)
	if _site_model_pending:
		# Construction scaffold/shell model work is deferred to presentation
		# hydration; only stage changes (or the first visual build) enqueue.
		if (
			_construction_visual == null or not is_instance_valid(_construction_visual)
			or _construction_visual.get_stage_index() < stage_now
		):
			BuildingVisualHydration.enqueue(self)
		return
	if _construction_visual != null and is_instance_valid(_construction_visual):
		_construction_visual.update_state(_construction_progress, _constructed)
	_refresh_aura_visual()


## Creates the staged construction visual under VisualRoot (after team visuals
## so its partial-shell duplicate picks up team-tinted materials).
func _ensure_construction_visual() -> void:
	if _visual_root == null or definition == null:
		return
	if _construction_visual == null or not is_instance_valid(_construction_visual):
		_construction_visual = BuildingConstructionVisual.new()
		_construction_visual.name = BuildingConstructionVisual.NODE_NAME
		_visual_root.add_child(_construction_visual)
	_construction_visual.configure(_primary_model, definition)


## Creates/updates or removes the aura visual for the current definition.
func _ensure_aura_visual() -> void:
	if definition == null or not definition.has_aura():
		if _aura_visual != null and is_instance_valid(_aura_visual):
			_aura_visual.configure(self)
		return
	if _aura_visual == null or not is_instance_valid(_aura_visual):
		_aura_visual = BuildingAuraVisual.attach(self)
	else:
		_aura_visual.configure(self)


func _refresh_aura_visual() -> void:
	if _aura_visual != null and is_instance_valid(_aura_visual):
		_aura_visual.refresh()
